# Scaling with the number of pages

Shows how the time grows with the number of pages, and whether to ask for many pages in one call
or for one page per call.

The suite uses two files:

- **The book**: 4 MB and 17 pages. Ten of them are full of text (1,500 to 2,700 characters each).
  The other 7 hold little or no text.
- **The long copy**: 100 pages, 0.4 MB. It holds the 10 full pages of the book, 10 times over. The
  suite builds it, because the book is too short to show what happens past 10 full pages.

Compare the same row for 50 and 100 full pages to see how the time changes when the page
count doubles. To see what the 7 pages with little or no text add, compare "whole book"
with "10 full pages" in the rows for one call.

**One call or one per page?** Compare the two `extract_text/3` rows for the same input.
Subtract the median for "one call" from the median for "one call per page" to find
the change in total time. Each call includes opening the file.

**How many pages fit in one call?** Choose the "one call" row for text or words. Convert
its median to milliseconds and divide by the number of pages to get the time per page.
Divide the default `:timeout` of 5,000 ms by that time to estimate how many pages fit.

The suite uses `timeout: :infinity`. Check the Samples column before you rely on the
estimate. Use smaller batches or set a longer `:timeout` to allow for slower pages.
Each call gets its own timeout, which includes time spent waiting for the server.

These numbers come from one machine at one point in time. The end of the page says
[how they were measured](#how-this-was-measured), and the [overview](overview.md) explains how to
read them. The [full HTML report](benchmarks/scaling/index.html) has a page with more graphs for
every scenario.

## Results



### 1 full page (book)

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call</td>
    <td style="white-space: nowrap; text-align: right">14.03</td>
    <td style="white-space: nowrap; text-align: right">71.26 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;23.42%</td>
    <td style="white-space: nowrap; text-align: right">66.59 ms</td>
    <td style="white-space: nowrap; text-align: right">146.63 ms</td>
    <td style="white-space: nowrap; text-align: right">281</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call per page</td>
    <td style="white-space: nowrap; text-align: right">13.57</td>
    <td style="white-space: nowrap; text-align: right">73.67 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;24.58%</td>
    <td style="white-space: nowrap; text-align: right">69.28 ms</td>
    <td style="white-space: nowrap; text-align: right">150.58 ms</td>
    <td style="white-space: nowrap; text-align: right">272</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3, one call</td>
    <td style="white-space: nowrap; text-align: right">11.34</td>
    <td style="white-space: nowrap; text-align: right">88.16 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;18.62%</td>
    <td style="white-space: nowrap; text-align: right">83.74 ms</td>
    <td style="white-space: nowrap; text-align: right">150.07 ms</td>
    <td style="white-space: nowrap; text-align: right">227</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">extract_text/3, one call</td>
    <td style="white-space: nowrap;text-align: right">14.03</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call per page</td>
    <td style="white-space: nowrap; text-align: right">13.57</td>
    <td style="white-space: nowrap; text-align: right">1.03x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3, one call</td>
    <td style="white-space: nowrap; text-align: right">11.34</td>
    <td style="white-space: nowrap; text-align: right">1.24x</td>
  </tr>

</table>


<iframe src="benchmarks/scaling/index_1_full_page__book__comparison.html" title="Graphs for 1 full page (book)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/scaling/index_1_full_page__book__comparison.html)


### 2 full pages (book)

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call</td>
    <td style="white-space: nowrap; text-align: right">7.49</td>
    <td style="white-space: nowrap; text-align: right">133.54 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;20.88%</td>
    <td style="white-space: nowrap; text-align: right">121.72 ms</td>
    <td style="white-space: nowrap; text-align: right">221.23 ms</td>
    <td style="white-space: nowrap; text-align: right">150</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call per page</td>
    <td style="white-space: nowrap; text-align: right">6.75</td>
    <td style="white-space: nowrap; text-align: right">148.09 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;17.12%</td>
    <td style="white-space: nowrap; text-align: right">139.42 ms</td>
    <td style="white-space: nowrap; text-align: right">232.57 ms</td>
    <td style="white-space: nowrap; text-align: right">136</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3, one call</td>
    <td style="white-space: nowrap; text-align: right">5.92</td>
    <td style="white-space: nowrap; text-align: right">168.98 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;16.35%</td>
    <td style="white-space: nowrap; text-align: right">159.96 ms</td>
    <td style="white-space: nowrap; text-align: right">256.74 ms</td>
    <td style="white-space: nowrap; text-align: right">119</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">extract_text/3, one call</td>
    <td style="white-space: nowrap;text-align: right">7.49</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call per page</td>
    <td style="white-space: nowrap; text-align: right">6.75</td>
    <td style="white-space: nowrap; text-align: right">1.11x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3, one call</td>
    <td style="white-space: nowrap; text-align: right">5.92</td>
    <td style="white-space: nowrap; text-align: right">1.27x</td>
  </tr>

</table>


<iframe src="benchmarks/scaling/index_2_full_pages__book__comparison.html" title="Graphs for 2 full pages (book)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/scaling/index_2_full_pages__book__comparison.html)


### 5 full pages (book)

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call</td>
    <td style="white-space: nowrap; text-align: right">3.13</td>
    <td style="white-space: nowrap; text-align: right">319.99 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;12.70%</td>
    <td style="white-space: nowrap; text-align: right">295.44 ms</td>
    <td style="white-space: nowrap; text-align: right">407.95 ms</td>
    <td style="white-space: nowrap; text-align: right">63</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call per page</td>
    <td style="white-space: nowrap; text-align: right">2.77</td>
    <td style="white-space: nowrap; text-align: right">360.47 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;10.44%</td>
    <td style="white-space: nowrap; text-align: right">346.83 ms</td>
    <td style="white-space: nowrap; text-align: right">443.63 ms</td>
    <td style="white-space: nowrap; text-align: right">56</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3, one call</td>
    <td style="white-space: nowrap; text-align: right">2.47</td>
    <td style="white-space: nowrap; text-align: right">405.52 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;9.45%</td>
    <td style="white-space: nowrap; text-align: right">391.84 ms</td>
    <td style="white-space: nowrap; text-align: right">514.20 ms</td>
    <td style="white-space: nowrap; text-align: right">50</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">extract_text/3, one call</td>
    <td style="white-space: nowrap;text-align: right">3.13</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call per page</td>
    <td style="white-space: nowrap; text-align: right">2.77</td>
    <td style="white-space: nowrap; text-align: right">1.13x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3, one call</td>
    <td style="white-space: nowrap; text-align: right">2.47</td>
    <td style="white-space: nowrap; text-align: right">1.27x</td>
  </tr>

</table>


<iframe src="benchmarks/scaling/index_5_full_pages__book__comparison.html" title="Graphs for 5 full pages (book)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/scaling/index_5_full_pages__book__comparison.html)


### 10 full pages (book)

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call</td>
    <td style="white-space: nowrap; text-align: right">1.67</td>
    <td style="white-space: nowrap; text-align: right">597.77 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;8.95%</td>
    <td style="white-space: nowrap; text-align: right">602.31 ms</td>
    <td style="white-space: nowrap; text-align: right">673.75 ms</td>
    <td style="white-space: nowrap; text-align: right">34</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call per page</td>
    <td style="white-space: nowrap; text-align: right">1.65</td>
    <td style="white-space: nowrap; text-align: right">606.53 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;6.21%</td>
    <td style="white-space: nowrap; text-align: right">618.72 ms</td>
    <td style="white-space: nowrap; text-align: right">718.21 ms</td>
    <td style="white-space: nowrap; text-align: right">34</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3, one call</td>
    <td style="white-space: nowrap; text-align: right">1.44</td>
    <td style="white-space: nowrap; text-align: right">695.84 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;6.85%</td>
    <td style="white-space: nowrap; text-align: right">705.08 ms</td>
    <td style="white-space: nowrap; text-align: right">761.43 ms</td>
    <td style="white-space: nowrap; text-align: right">29</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">extract_text/3, one call</td>
    <td style="white-space: nowrap;text-align: right">1.67</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call per page</td>
    <td style="white-space: nowrap; text-align: right">1.65</td>
    <td style="white-space: nowrap; text-align: right">1.01x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3, one call</td>
    <td style="white-space: nowrap; text-align: right">1.44</td>
    <td style="white-space: nowrap; text-align: right">1.16x</td>
  </tr>

</table>


<iframe src="benchmarks/scaling/index_10_full_pages__book__comparison.html" title="Graphs for 10 full pages (book)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/scaling/index_10_full_pages__book__comparison.html)


### 50 full pages (long copy)

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call</td>
    <td style="white-space: nowrap; text-align: right">0.36</td>
    <td style="white-space: nowrap; text-align: right">2.79 s</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;5.08%</td>
    <td style="white-space: nowrap; text-align: right">2.82 s</td>
    <td style="white-space: nowrap; text-align: right">3.04 s</td>
    <td style="white-space: nowrap; text-align: right">8</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3, one call</td>
    <td style="white-space: nowrap; text-align: right">0.30</td>
    <td style="white-space: nowrap; text-align: right">3.36 s</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;2.75%</td>
    <td style="white-space: nowrap; text-align: right">3.34 s</td>
    <td style="white-space: nowrap; text-align: right">3.54 s</td>
    <td style="white-space: nowrap; text-align: right">6</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call per page</td>
    <td style="white-space: nowrap; text-align: right">0.25</td>
    <td style="white-space: nowrap; text-align: right">3.96 s</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;1.60%</td>
    <td style="white-space: nowrap; text-align: right">3.93 s</td>
    <td style="white-space: nowrap; text-align: right">4.06 s</td>
    <td style="white-space: nowrap; text-align: right">6</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">extract_text/3, one call</td>
    <td style="white-space: nowrap;text-align: right">0.36</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3, one call</td>
    <td style="white-space: nowrap; text-align: right">0.30</td>
    <td style="white-space: nowrap; text-align: right">1.21x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call per page</td>
    <td style="white-space: nowrap; text-align: right">0.25</td>
    <td style="white-space: nowrap; text-align: right">1.42x</td>
  </tr>

</table>


<iframe src="benchmarks/scaling/index_50_full_pages__long_copy__comparison.html" title="Graphs for 50 full pages (long copy)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/scaling/index_50_full_pages__long_copy__comparison.html)


### 100 full pages (long copy)

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call</td>
    <td style="white-space: nowrap; text-align: right">0.177</td>
    <td style="white-space: nowrap; text-align: right">5.64 s</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;3.01%</td>
    <td style="white-space: nowrap; text-align: right">5.61 s</td>
    <td style="white-space: nowrap; text-align: right">5.86 s</td>
    <td style="white-space: nowrap; text-align: right">4</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3, one call</td>
    <td style="white-space: nowrap; text-align: right">0.150</td>
    <td style="white-space: nowrap; text-align: right">6.68 s</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;1.04%</td>
    <td style="white-space: nowrap; text-align: right">6.64 s</td>
    <td style="white-space: nowrap; text-align: right">6.76 s</td>
    <td style="white-space: nowrap; text-align: right">3</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call per page</td>
    <td style="white-space: nowrap; text-align: right">0.127</td>
    <td style="white-space: nowrap; text-align: right">7.90 s</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;0.23%</td>
    <td style="white-space: nowrap; text-align: right">7.89 s</td>
    <td style="white-space: nowrap; text-align: right">7.92 s</td>
    <td style="white-space: nowrap; text-align: right">3</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">extract_text/3, one call</td>
    <td style="white-space: nowrap;text-align: right">0.177</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3, one call</td>
    <td style="white-space: nowrap; text-align: right">0.150</td>
    <td style="white-space: nowrap; text-align: right">1.18x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call per page</td>
    <td style="white-space: nowrap; text-align: right">0.127</td>
    <td style="white-space: nowrap; text-align: right">1.4x</td>
  </tr>

</table>


<iframe src="benchmarks/scaling/index_100_full_pages__long_copy__comparison.html" title="Graphs for 100 full pages (long copy)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/scaling/index_100_full_pages__long_copy__comparison.html)


### whole book (17 pages)

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call</td>
    <td style="white-space: nowrap; text-align: right">1.56</td>
    <td style="white-space: nowrap; text-align: right">640.86 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;8.93%</td>
    <td style="white-space: nowrap; text-align: right">646.15 ms</td>
    <td style="white-space: nowrap; text-align: right">749.66 ms</td>
    <td style="white-space: nowrap; text-align: right">32</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call per page</td>
    <td style="white-space: nowrap; text-align: right">1.41</td>
    <td style="white-space: nowrap; text-align: right">708.84 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;4.65%</td>
    <td style="white-space: nowrap; text-align: right">715.45 ms</td>
    <td style="white-space: nowrap; text-align: right">773.61 ms</td>
    <td style="white-space: nowrap; text-align: right">29</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3, one call</td>
    <td style="white-space: nowrap; text-align: right">1.30</td>
    <td style="white-space: nowrap; text-align: right">770.81 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;10.72%</td>
    <td style="white-space: nowrap; text-align: right">760.02 ms</td>
    <td style="white-space: nowrap; text-align: right">1117.04 ms</td>
    <td style="white-space: nowrap; text-align: right">26</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">extract_text/3, one call</td>
    <td style="white-space: nowrap;text-align: right">1.56</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3, one call per page</td>
    <td style="white-space: nowrap; text-align: right">1.41</td>
    <td style="white-space: nowrap; text-align: right">1.11x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3, one call</td>
    <td style="white-space: nowrap; text-align: right">1.30</td>
    <td style="white-space: nowrap; text-align: right">1.2x</td>
  </tr>

</table>


<iframe src="benchmarks/scaling/index_whole_book__17_pages__comparison.html" title="Graphs for whole book (17 pages)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/scaling/index_whole_book__17_pages__comparison.html)



## How this was measured

| | |
| --- | --- |
| Date | 2026-12-24 03:17 UTC |
| Commit | f7d59b7 |
| Machine | AMD Ryzen 5 3600X 6-Core Processor, 8 cores, 23.47 GB memory |
| System | Linux 6.18.66 |
| Elixir | 1.20.5 on Erlang/OTP 29.2 |
| Python | 3.15.3 |
| pdfplumber | 0.11.11 |
| Mode | full |
| Run times | 1 s of warmup and 20 s of measurement per scenario, 8 min 4 s in total |
| Load | 7.36 at the start and 1.73 at the end (1-minute average) |